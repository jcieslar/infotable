class UsersController < ApplicationController
  def index
    # The infotable helper will handle rendering the table
  end

  # The row_detail of DetailedUsersTable
  def details
    @user = User.find(params[:id])
  end
end
